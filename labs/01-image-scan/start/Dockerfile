FROM python:3.8

ENV AWS_ACCESS_KEY_ID=AKIAQ7XZ4M2N8K5R3T6W
ENV AWS_SECRET_ACCESS_KEY=q8Vt2LmN4pXr7KsW9bYc3HdF6gJz1QeA5uTo0RiE
ENV GITHUB_TOKEN=ghp_R4nd0mF4k3T0k3nF0rTh3L4bXq9Wv2Ls8Kp1

ADD . /app
WORKDIR /app

RUN apt-get update && apt-get install -y curl vim netcat-traditional
RUN pip install -r requirements.txt

EXPOSE 8080
CMD python app.py
